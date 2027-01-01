package com.liangqian.server.config;

import com.liangqian.server.pojo.enums.BillSource;
import com.liangqian.server.pojo.enums.BookMemberRole;
import com.liangqian.server.pojo.enums.BookMemberStatus;
import com.liangqian.server.pojo.enums.BookType;
import com.liangqian.server.pojo.enums.InviteStatus;
import com.liangqian.server.pojo.enums.MediaUsageType;
import com.liangqian.server.pojo.enums.MemberRemoveReason;
import com.liangqian.server.pojo.enums.SyncEntityType;
import com.liangqian.server.pojo.enums.SyncOpType;
import com.liangqian.server.pojo.enums.TransactionType;
import com.liangqian.server.pojo.enums.UserGender;
import com.liangqian.server.pojo.enums.UserStatus;
import com.mybatisflex.core.mybatis.FlexConfiguration;
import com.mybatisflex.spring.boot.ConfigurationCustomizer;
import lombok.extern.slf4j.Slf4j;
import org.apache.ibatis.type.TypeHandlerRegistry;
import org.springframework.stereotype.Component;

import java.util.UUID;

/**
 * MyBatis-Flex 自定义类型处理器注册配置。
 * <p>
 * 显式注册 PostgreSQL 原生 {@code uuid} 列处理器与业务枚举处理器，确保实体属性与数据库列类型精确互转。
 */
@Slf4j
@Component
public class MybatisFlexTypeHandlerConfig implements ConfigurationCustomizer {

    @Override
    public void customize(FlexConfiguration configuration) {
        TypeHandlerRegistry registry = configuration.getTypeHandlerRegistry();
        registry.register(UUID.class, new UuidTypeHandler());
        registry.register(UserStatus.class, new DbEnumTypeHandler<>(UserStatus.class));
        registry.register(UserGender.class, new DbEnumTypeHandler<>(UserGender.class));
        registry.register(BookType.class, new DbEnumTypeHandler<>(BookType.class));
        registry.register(BookMemberRole.class, new DbEnumTypeHandler<>(BookMemberRole.class));
        registry.register(BookMemberStatus.class, new DbEnumTypeHandler<>(BookMemberStatus.class));
        registry.register(MemberRemoveReason.class, new DbEnumTypeHandler<>(MemberRemoveReason.class));
        registry.register(InviteStatus.class, new DbEnumTypeHandler<>(InviteStatus.class));
        registry.register(TransactionType.class, new DbEnumTypeHandler<>(TransactionType.class));
        registry.register(BillSource.class, new DbEnumTypeHandler<>(BillSource.class));
        registry.register(MediaUsageType.class, new DbEnumTypeHandler<>(MediaUsageType.class));
        registry.register(SyncOpType.class, new DbEnumTypeHandler<>(SyncOpType.class));
        registry.register(SyncEntityType.class, new DbEnumTypeHandler<>(SyncEntityType.class));
        log.info("MyBatis-Flex 自定义类型处理器注册完成：UUID 与 12 个业务枚举");
    }
}
